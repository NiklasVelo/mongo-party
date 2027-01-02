extends RefCounted
## Alle Stellschrauben für Waffen, Gegenstände und Beute im Battle Royale an einer Stelle.
## Entfernungen in Metern, Zeiten in Sekunden. Nur Werte und Würfeln, keine Szene.
##
## Ein Gegenstand ist ein Dictionary:
##   { "kind": "rifle", "rarity": Rarity (-1 = keine), "ammo", "reserve" (-1 = unbegrenzt), "count" }

# --- Seltenheit ---
enum Rarity { GRAY, GREEN, BLUE, PURPLE, GOLD }

const RARITY_NAMES: Array[String] = ["Grau", "Grün", "Blau", "Lila", "Gold"] # loc
const RARITY_COLORS: Array[Color] = [
	Color(0.68, 0.7, 0.72), Color(0.25, 0.85, 0.3), Color(0.25, 0.55, 1.0), Color(0.72, 0.3, 1.0), Color(1.0, 0.75, 0.15),
]
const NO_RARITY_COLOR := Color(0.9, 0.95, 0.9)
## Schaden je Stufe. Blau ist die Grundlage: genau die Werte aus WEAPONS.
const RARITY_DAMAGE: Array[float] = [0.9, 0.95, 1.0, 1.05, 1.1]
## Wie oft welche Stufe (grau, grün, blau, lila, gold), in Prozent.
const RARITY_WEIGHTS: Array[float] = [35, 30, 20, 11, 4]

# --- Waffen ---
## chance: Anteil an allen gefundenen Waffen (%). damage: je Kugel. spread: Streuung in Grad
## (aus der Hüfte / gezielt). head: Kopftreffer. auto: Dauerfeuer. rarity: eigene Anteile der
## Stufen statt RARITY_WEIGHTS. reserve: Schuss zum Nachladen (-1 = unbegrenzt).
const WEAPONS := {
	"pistol": { "name": "Pistole", "chance": 25.0, "damage": 25.0, "pellets": 1, "mag": 12, "cooldown": 0.25, # loc
		"reload": 1.2, "reserve": -1, "head": 1.5, "spread": 1.6, "spread_aim": 0.5, "range": 120.0, "auto": false,
		"rarity": [45, 35, 20, 0, 0] },
	"smg": { "name": "Maschinenpistole", "chance": 23.0, "damage": 12.0, "pellets": 1, "mag": 30, "cooldown": 0.08,
		"reload": 1.8, "reserve": -1, "head": 1.5, "spread": 4.0, "spread_aim": 2.4, "range": 90.0, "auto": true },
	"rifle": { "name": "Sturmgewehr", "chance": 23.0, "damage": 22.0, "pellets": 1, "mag": 30, "cooldown": 0.15,
		"reload": 2.2, "reserve": -1, "head": 1.5, "spread": 2.2, "spread_aim": 0.6, "range": 200.0, "auto": true },
	"shotgun": { "name": "Schrotflinte", "chance": 23.0, "damage": 11.0, "pellets": 8, "mag": 5, "cooldown": 0.9,
		"reload": 3.0, "reserve": -1, "head": 1.5, "spread": 5.5, "spread_aim": 4.5, "range": 35.0, "auto": false },
	"sniper": { "name": "Sniper", "chance": 4.0, "damage": 110.0, "pellets": 1, "mag": 5, "cooldown": 2.2,
		"reload": 2.5, "reserve": -1, "head": 2.0, "spread": 4.0, "spread_aim": 0.0, "range": 300.0, "auto": false,
		"rarity": [0, 0, 0, 75, 25] },
	"rocket": { "name": "Raketenwerfer", "chance": 2.0, "damage": 100.0, "pellets": 1, "mag": 1, "cooldown": 0.5,
		"reload": 3.0, "reserve": 4, "head": 1.0, "spread": 0.5, "spread_aim": 0.0, "range": 300.0, "auto": false,
		"rarity": [0, 0, 0, 0, 100] },
}

# --- Gegenstände ---
## chance: Anteil an allen gefundenen Gegenständen (%). stack: so viele passen auf einen Platz,
## found: so viele liegen an einer Fundstelle. use: Dauer der Benutzung.
const ITEMS := {
	"grenade": { "name": "Granate", "chance": 25.0, "stack": 3, "found": 2, "use": 0.0, "color": Color(0.5, 0.6, 0.3) }, # loc
	"bandage": { "name": "Verband", "chance": 25.0, "stack": 3, "found": 2, "use": 2.0, "color": Color(0.95, 0.9, 0.85) },
	"medkit": { "name": "Verbandskasten", "chance": 10.0, "stack": 1, "found": 1, "use": 5.0, "color": Color(0.35, 0.9, 0.45) },
	"shield": { "name": "Schildtrank", "chance": 40.0, "stack": 2, "found": 1, "use": 3.0, "color": Color(0.3, 0.6, 1.0) },
}
## Neue Arten immer hinten anhängen: Der Index geht übers Netz (pack/unpack).
const KINDS: Array[String] = ["pistol", "smg", "rifle", "shotgun", "sniper", "rocket", "grenade", "bandage", "medkit", "shield", "knife"]
## Der erste Platz (Index 0) gehört dem Messer (Taste F, Aktion melee), die übrigen fünf der Beute.
const SLOTS := 6
const KNIFE_SLOT := 0

# --- Messer ---
## Jeder hat es ab dem Absprung fest auf dem ersten Platz: nicht ablegbar, nicht tauschbar, liegt nie in
## Kisten oder am Boden. Grau, also schwach. range: Reichweite ab der Brust bis zur Trefferzone,
## cone: halber Öffnungswinkel vor der Figur (Grad).
const KNIFE := { "name": "Messer", "damage": 20.0, "cooldown": 0.6, "range": 1.6, "cone": 60.0 } # loc

const MAX_HEALTH := 100.0
const MAX_SHIELD := 100.0
const BANDAGE_HEALTH := 30.0
const SHIELD_POTION := 50.0
## Lauftempo (Faktor auf das übliche Tempo der Spielfigur).
const RUN_SPEED := 0.93
## Tempo beim Heilen bzw. Zielen (Faktor, zusätzlich zu RUN_SPEED).
const USE_SPEED := 0.5
const AIM_SPEED := 0.7
## So schnell läuft beim Heilen nach Meinung des Servers höchstens jemand (m/s, mit Spielraum).
const USE_MAX_RUN := 4.6

# --- Am Boden und Wiederbeleben (Team) ---
const DOWN_TIME := 25.0
## So lange nach dem Umfallen kann einem nichts etwas anhaben (Waffen, Explosionen, Zone).
const DOWN_GUARD := 1.0
## Jeder weitere Treffer kostet so viel Restzeit.
const DOWN_HIT := 5.0
const REVIVE_TIME := 5.0
const REVIVE_HEALTH := 30.0
## Außerhalb der Zone läuft die Restzeit so viel schneller (Zonenschaden gibt es am Boden nicht).
const DOWN_ZONE_SPEED := 2.0
## Reichweite zum Aufhelfen: so weit bietet es das Spiel an, so weit lässt es der Server zu.
const REVIVE_REACH := 2.0
const REVIVE_SERVER_REACH := 3.0
## Kriechtempo (Faktor) und was der Server höchstens annimmt (m/s, mit Spielraum).
const CRAWL_SPEED := 0.2
const CRAWL_MAX_RUN := 2.2

# --- Explosionen ---
const BLAST_RADIUS := 5.0
## Bis hier (m) zählt der volle Schaden, danach fällt er bis BLAST_RADIUS auf null.
const BLAST_FULL := 1.0
const GRENADE_DAMAGE := 80.0
const GRENADE_FUSE := 2.5
## Wurf: Tempo in Blickrichtung plus etwas Auftrieb. Beides mal Wurzel aus 1,5 (vorher 15 und 3),
## damit die Granate 1,5-mal so weit fliegt.
const GRENADE_SPEED := 18.4
const GRENADE_LIFT := 3.7
const GRENADE_COOLDOWN := 0.8
const ROCKET_SPEED := 40.0

# --- Beute ---
const CHESTS := 40
const GROUND_SPOTS := 60
## Große Insel: vierfache Fläche, aber dreimal so viel Beute. Gut die Hälfte liegt in den Häusern der Orte, im Freien bleibt es lockerer.
const BIG_CHESTS := 120
const BIG_GROUND_SPOTS := 180
## Anteil der Fundstellen am Boden, an denen eine Waffe liegt.
const GROUND_WEAPON_CHANCE := 0.5
## Lootdrops je Runde: fester Zeitraum je Drop (s nach Spielbeginn); der letzte kommt nur mit
## LAST_DROP_CHANCE, also zwei oder drei. Alle fallen in den Kreis, in den die Zone als Nächstes schrumpft.
const DROP_TIMES: Array = [[60.0, 80.0], [140.0, 160.0], [212.0, 225.0]]
## Große Insel: einer mehr, im Takt ihrer Zone
const BIG_DROP_TIMES: Array = [[55.0, 75.0], [155.0, 175.0], [232.0, 248.0], [296.0, 308.0]]
const LAST_DROP_CHANCE := 0.5
## Fallhöhe und Tempo am Fallschirm: 12 s vom Ansagen bis zur Landung.
const DROP_HEIGHT := 60.0
const DROP_SPEED := 5.0
## Reichweite für Aufheben und Öffnen: so weit bietet es das Spiel an ...
const REACH := 2.4
## ... und so weit lässt es der Server zu (Netzwerkruckler).
const SERVER_REACH := 3.4
## So lange (s) hebt jemand, was er gerade selbst abgelegt hat, nicht wieder auf (alle anderen sofort).
const PICKUP_LOCK := 1.5
## Spielraum für Zeitprüfungen (Feuerrate).
const TIME_GRACE := 0.12


# --- Würfeln -----------------------------------------------------------------------------

## Zufälliger Index nach Gewichten.
static func pick_weighted(weights: Array, rng: RandomNumberGenerator) -> int:
	var total := 0.0
	for w: float in weights:
		total += w
	var roll := rng.randf() * total
	for i in weights.size():
		roll -= weights[i]
		if roll < 0.0 and weights[i] > 0.0:
			return i
	for i in range(weights.size() - 1, -1, -1): # Rundung: letzter mit Gewicht
		if weights[i] > 0.0:
			return i
	return 0


static func _pick_kind(table: Dictionary, rng: RandomNumberGenerator) -> String:
	var kinds := table.keys()
	return kinds[pick_weighted(kinds.map(func(k: String) -> float: return table[k]["chance"]), rng)]


static func rarity_weights(kind: String) -> Array:
	return WEAPONS[kind].get("rarity", RARITY_WEIGHTS)


static func roll_weapon(rng: RandomNumberGenerator) -> Dictionary:
	var kind := _pick_kind(WEAPONS, rng)
	return make_item(kind, pick_weighted(rarity_weights(kind), rng))


static func roll_item(rng: RandomNumberGenerator) -> Dictionary:
	var kind := _pick_kind(ITEMS, rng)
	return make_item(kind, -1, ITEMS[kind]["found"])


## Inhalt einer Kiste: eine Waffe und ein Gegenstand.
static func roll_chest(rng: RandomNumberGenerator) -> Array:
	return [roll_weapon(rng), roll_item(rng)]


## Lootdrop: immer eine lila oder goldene Waffe, dazu Heilung oder Schild. Waffe und Stufe sind
## unter den erlaubten so verteilt wie sonst auch.
static func roll_drop(rng: RandomNumberGenerator) -> Array:
	var kinds := WEAPONS.keys().filter(func(k: String) -> bool:
		return rarity_weights(k)[Rarity.PURPLE] + rarity_weights(k)[Rarity.GOLD] > 0)
	var kind: String = kinds[pick_weighted(kinds.map(func(k: String) -> float: return WEAPONS[k]["chance"]), rng)]
	var weights := rarity_weights(kind)
	var rarity := pick_weighted([0, 0, 0, weights[Rarity.PURPLE], weights[Rarity.GOLD]], rng)
	var help: String = ["medkit", "shield", "bandage"][rng.randi() % 3]
	return [make_item(kind, rarity), make_item(help, -1, ITEMS[help]["stack"])]


## Wann die Lootdrops dieser Runde kommen.
static func roll_drop_times(rng: RandomNumberGenerator, big := false) -> Array[float]:
	var plan: Array = BIG_DROP_TIMES if big else DROP_TIMES
	var times: Array[float] = []
	for i in plan.size():
		if i < plan.size() - 1 or rng.randf() < LAST_DROP_CHANCE:
			times.append(rng.randf_range(plan[i][0], plan[i][1]))
	return times


## Fundstelle am Boden: Waffe oder Gegenstand.
static func roll_ground(rng: RandomNumberGenerator) -> Dictionary:
	return roll_weapon(rng) if rng.randf() < GROUND_WEAPON_CHANCE else roll_item(rng)


# --- Gegenstände -------------------------------------------------------------------------

static func make_item(kind: String, rarity := -1, count := 1) -> Dictionary:
	if kind == "knife":
		return { "kind": kind, "rarity": Rarity.GRAY, "ammo": 0, "reserve": 0, "count": 1 }
	if WEAPONS.has(kind):
		return { "kind": kind, "rarity": rarity, "ammo": WEAPONS[kind]["mag"], "reserve": WEAPONS[kind]["reserve"], "count": 1 }
	return { "kind": kind, "rarity": -1, "ammo": 0, "reserve": 0, "count": count }


static func is_weapon(item: Dictionary) -> bool:
	return WEAPONS.has(item.get("kind", ""))


static func is_knife(item: Dictionary) -> bool:
	return item.get("kind", "") == "knife"


## Name ohne Stufe und Anzahl, in der eigenen Sprache.
static func title(kind: String) -> String:
	if kind == "knife":
		return Loc.t(KNIFE["name"])
	return Loc.t(WEAPONS[kind]["name"] if WEAPONS.has(kind) else ITEMS[kind]["name"])


## Anzeigename, bei Waffen mit Stufe, z. B. „Sturmgewehr (Lila)“ oder „Granate x2“.
static func label(item: Dictionary) -> String:
	if item.is_empty():
		return ""
	if is_weapon(item) or is_knife(item):
		return "%s (%s)" % [title(item["kind"]), Loc.t(RARITY_NAMES[item["rarity"]])]
	var text := title(item["kind"])
	return text if item["count"] <= 1 else "%s x%d" % [text, item["count"]]


static func color(item: Dictionary) -> Color:
	return RARITY_COLORS[item["rarity"]] if is_weapon(item) or is_knife(item) else NO_RARITY_COLOR


## Schaden einer Kugel bzw. Rakete.
static func damage(kind: String, rarity: int, head := false) -> float:
	return WEAPONS[kind]["damage"] * RARITY_DAMAGE[rarity] * (WEAPONS[kind]["head"] if head else 1.0)


## Schaden eines Messerstichs (grau).
static func knife_damage() -> float:
	return KNIFE["damage"]


## Anteil des Schadens einer Explosion in dieser Entfernung (0..1).
static func blast_factor(distance: float) -> float:
	return clampf(1.0 - (distance - BLAST_FULL) / (BLAST_RADIUS - BLAST_FULL), 0.0, 1.0)


## Für das Netz: ein Gegenstand als fünf kleine Zahlen; leer = Art -1.
static func pack(items: Array) -> PackedInt32Array:
	var data := PackedInt32Array()
	for item: Dictionary in items:
		if item.is_empty():
			data.append_array([-1, 0, 0, 0, 0])
		else:
			data.append_array([KINDS.find(item["kind"]), item["rarity"], item["ammo"], item["reserve"], item["count"]])
	return data


static func unpack(data: PackedInt32Array) -> Array:
	var items: Array = []
	for i in range(0, data.size() - 4, 5):
		if data[i] < 0 or data[i] >= KINDS.size():
			items.append({})
		else:
			items.append({ "kind": KINDS[data[i]], "rarity": data[i + 1], "ammo": data[i + 2],
					"reserve": data[i + 3], "count": data[i + 4] })
	return items
