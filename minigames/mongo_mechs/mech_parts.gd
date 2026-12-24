extends RefCounted
## Mongo-Mechs: alle Teile und ihre Werte, dazu die Rechnungen, die auf allen Rechnern gleich sein
## müssen (Werte eines Mechs, Schussfächer, Flugbahn bis zur Wand, Treffer am Mech). Ohne Knoten und
## ohne Autoloads, damit der Test sie direkt prüfen kann.
##
## Ein Mech besteht aus vier Teilen: Beine (Tempo, Sprung, Panzerung), Arm (Schild, Schlag, Düse,
## Reparatur oder Ladehilfe), Waffe und Modul (Sonderfähigkeit auf Knopfdruck, auf dem Rücken). Vor jeder Partie lost der Server je Platz OPTIONS Teile aus.

## So viele Teile stehen je Platz zur Auswahl.
const OPTIONS := 3
const SLOTS: Array[String] = ["legs", "arm", "weapon", "module"]
const SLOT_NAMES := { "legs": "Beine", "arm": "Arm", "weapon": "Waffe", "module": "Modul" } # loc

## Grundwerte jedes Mechs
const BASE_HP := 100.0
## Mechs sind so viel größer als ihr Bauplan in mech_look.gd (die Spielfigur bleibt gleich groß).
const SCALE := 1.3
## Halbe Breite des Mechs (Treffer, Abstand zu anderen Mechs).
const RADIUS := 1.35
## So hoch ragt die Spielfigur über ihren Sitz.
const PILOT_HEIGHT := 1.9

## Beine. speed = Faktor auf das Lauftempo der Figur, jump = Faktor auf die Sprunghöhe
## (0 = kann nicht springen), hp = zusätzliche Panzerung, hip = Höhe des Rumpfs (Optik, Mündung).
const LEGS := { # loc
	"laeufer": { "name": "Läuferbeine", "speed": 1.05, "jump": 1.0, "hp": 15.0, "hip": 1.45,
			"text": "Ausgewogen, gut zu Fuß" },
	"spinne": { "name": "Spinnenbeine", "speed": 1.2, "jump": 1.2, "hp": -10.0, "hip": 1.2,
			"text": "Flink und sprunggewaltig, aber dünn" },
	"ketten": { "name": "Kettenlaufwerk", "speed": 0.8, "jump": 0.0, "hp": 45.0, "hip": 0.95,
			"text": "Robust, springt aber nicht" },
	"raeder": { "name": "Räder", "speed": 1.38, "jump": 0.6, "hp": -20.0, "hip": 1.0,
			"text": "Am schnellsten, wenig Panzerung" },
	"stampfer": { "name": "Stampfer", "speed": 0.7, "jump": 0.55, "hp": 70.0, "hip": 1.35,
			"text": "Langsam wie ein Schrank, hält viel aus" },
}

## Arme. armor = so viel Schaden fängt er ab (0,3 = 30 %), regen = Lebenspunkte je Sekunde, wenn
## man REGEN_DELAY Sekunden nicht getroffen wurde, fire = Faktor auf die Feuerrate, speed = Faktor
## aufs Tempo, action = was {aim} (Rechtsklick) tut.
const ARMS := { # loc
	"schild": { "name": "Schildarm", "armor": 0.3, "speed": 0.94, "hp": 0.0, "regen": 0.0, "fire": 1.0, "action": "",
			"text": "Fängt 30 % jedes Treffers ab" },
	"faust": { "name": "Boxarm", "armor": 0.0, "speed": 1.0, "hp": 10.0, "regen": 0.0, "fire": 1.0, "action": "punch",
			"text": "Rechtsklick: harter Schlag mit Rückstoß" },
	"duese": { "name": "Düsenarm", "armor": 0.0, "speed": 1.0, "hp": 0.0, "regen": 0.0, "fire": 1.0, "action": "dash",
			"text": "Rechtsklick: Sprint in Laufrichtung" },
	"reparatur": { "name": "Reparaturarm", "armor": 0.0, "speed": 1.0, "hp": 0.0, "regen": 3.0, "fire": 1.0, "action": "",
			"text": "Repariert langsam bis 70 %, wenn er länger nicht getroffen wird" },
	"lader": { "name": "Ladearm", "armor": 0.0, "speed": 1.0, "hp": 0.0, "regen": 0.0, "fire": 1.35, "action": "",
			"text": "Waffe feuert 35 % schneller" },
}

## Waffen. damage je Geschoss, cooldown in s, speed in m/s, reach in m, pellets = Geschosse je Schuss
## (im Fächer spread rad), splash = Explosionsradius (0 = keiner). melee = Nahkampf (kein Geschoss).
const WEAPONS := { # loc
	"mg": { "name": "Maschinenkanone", "damage": 4.0, "cooldown": 0.13, "speed": 52.0, "reach": 24.0, "pellets": 1,
			"spread": 0.05, "splash": 0.0, "melee": false, "text": "Dauerfeuer, wenig Schaden je Treffer" },
	"rakete": { "name": "Raketenwerfer", "damage": 26.0, "cooldown": 1.35, "speed": 19.0, "reach": 34.0, "pellets": 1,
			"spread": 0.0, "splash": 3.2, "melee": false, "text": "Langsame Raketen, explodieren mit Flächenschaden" },
	"schrot": { "name": "Schrotkanone", "damage": 6.0, "cooldown": 0.95, "speed": 44.0, "reach": 13.0, "pellets": 6,
			"spread": 0.32, "splash": 0.0, "melee": false, "text": "Breiter Fächer, nur aus der Nähe stark" },
	"plasma": { "name": "Plasmawerfer", "damage": 17.0, "cooldown": 0.7, "speed": 32.0, "reach": 30.0, "pellets": 1,
			"spread": 0.0, "splash": 0.0, "melee": false, "text": "Kräftige Kugeln auf mittlere Entfernung" },
	"hammer": { "name": "Riesenhammer", "damage": 32.0, "cooldown": 1.05, "speed": 0.0, "reach": 4.2, "pellets": 1,
			"spread": 0.0, "splash": 0.0, "melee": true, "text": "Nahkampf: riesiger Schaden und Rückstoß" },
}

# Arm-Aktionen
const PUNCH_DAMAGE := 18.0
const PUNCH_REACH := 3.4
const PUNCH_COOLDOWN := 1.6
const DASH_COOLDOWN := 3.5
const DASH_SPEED := 17.0
## Halber Öffnungswinkel von Schlag und Hammer (rad).
const MELEE_ANGLE := 1.0
## Stoß (m/s) für Hammer und Boxarm
const HAMMER_KNOCK := 10.0
const PUNCH_KNOCK := 8.0
const KNOCK_UP := 3.0
## Reparatur setzt erst so lange nach dem letzten Treffer ein (s) und geht nur bis zu diesem Anteil der LP.
const REGEN_DELAY := 4.0
const REGEN_LIMIT := 0.7

## Module: Sonderfähigkeit auf {interact}. cooldown = Pause bis zum nächsten Mal, time = Dauer der Wirkung (s).
const MODULES := { # loc
	"kuppel": { "name": "Energiekuppel", "cooldown": 15.0, "time": 3.0, "text": "Fängt kurz fast allen Schaden ab" },
	"schock": { "name": "Schockwelle", "cooldown": 13.0, "time": 2.5, "text": "Bremst alle Gegner ringsum aus" },
	"drohne": { "name": "Kampfdrohne", "cooldown": 20.0, "time": 8.0, "text": "Fliegt mit und schießt von selbst" },
	"minen": { "name": "Minenleger", "cooldown": 6.0, "time": 25.0, "text": "Legt Minen, die bei Gegnern hochgehen" },
	"turbo": { "name": "Überladung", "cooldown": 16.0, "time": 4.0, "text": "Kurz schneller laufen und schießen" },
}
## Energiekuppel: so viel Schaden fängt sie ab.
const DOME_ARMOR := 0.85
## Schockwelle: Reichweite, Schaden, Tempo der Getroffenen.
const SHOCK_REACH := 8.0
const SHOCK_DAMAGE := 8.0
const SHOCK_SLOW := 0.5
## Drohne: Schaden je Schuss, Pause, Reichweite, Höhe über dem Boden.
const DRONE_DAMAGE := 2.5
const DRONE_EVERY := 0.4
const DRONE_REACH := 18.0
const DRONE_HEIGHT := 4.6
## Minen: Schaden, Umkreis der Explosion, Auslöser, scharf nach (s), so viele liegen höchstens je Spieler.
const MINE_DAMAGE := 24.0
const MINE_SPLASH := 3.4
const MINE_TRIGGER := 2.3
const MINE_ARM := 0.8
const MINE_MAX := 3
## Überladung: Tempo und Feuerrate.
const TURBO_SPEED := 1.3
const TURBO_FIRE := 1.6

## Halbe Kantenlänge der Arena: Je mehr Mechs, desto mehr Platz, auch je Mech.
const ARENA_BASE := 14.0
const ARENA_PER_PLAYER := 1.75


static func arena_half(count: int) -> float:
	return ARENA_BASE + ARENA_PER_PLAYER * count


static func part(slot: String, id: String) -> Dictionary:
	match slot:
		"legs":
			return LEGS.get(id, {})
		"arm":
			return ARMS.get(id, {})
		"weapon":
			return WEAPONS.get(id, {})
		"module":
			return MODULES.get(id, {})
	return {}


static func all_ids(slot: String) -> Array:
	match slot:
		"legs":
			return LEGS.keys()
		"arm":
			return ARMS.keys()
		"weapon":
			return WEAPONS.keys()
		"module":
			return MODULES.keys()
	return []


## Auswahl für eine Partie: je Platz OPTIONS verschiedene Teile, gemischt mit der Saat des Servers.
static func pick_options(seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var result := {}
	for slot in SLOTS:
		var ids: Array = all_ids(slot).duplicate()
		# Fisher-Yates mit eigener Saat (shuffle() nimmt den globalen Zufall)
		for i in range(ids.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var tmp: Variant = ids[i]
			ids[i] = ids[j]
			ids[j] = tmp
		var chosen: Array = ids.slice(0, OPTIONS)
		result[slot] = chosen
	# Mindestens eine Fernwaffe, sonst stünden womöglich alle nur mit dem Hammer da
	var weapons: Array = result["weapon"]
	if weapons.all(func(w: String) -> bool: return WEAPONS[w]["melee"]):
		weapons[0] = "plasma"
	return result


## Ist das eine gültige Wahl aus den Optionen?
static func is_valid_choice(options: Dictionary, slot: String, id: String) -> bool:
	return options.has(slot) and (options[slot] as Array).has(id)


## Zufällige Ausstattung aus den Optionen.
static func random_loadout(options: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var result := {}
	for slot in SLOTS:
		var ids: Array = options.get(slot, all_ids(slot))
		result[slot] = ids[rng.randi_range(0, ids.size() - 1)]
	return result


## Alle Werte eines Mechs aus seinen Teilen.
static func stats(loadout: Dictionary) -> Dictionary:
	var legs: Dictionary = LEGS.get(loadout.get("legs", ""), LEGS["laeufer"])
	var arm: Dictionary = ARMS.get(loadout.get("arm", ""), ARMS["schild"])
	var weapon: Dictionary = WEAPONS.get(loadout.get("weapon", ""), WEAPONS["mg"])
	var hip: float = legs["hip"]
	var fire: float = arm["fire"]
	var seat := (hip + 0.92) * SCALE
	return {
		"hp": BASE_HP + float(legs["hp"]) + float(arm["hp"]),
		"speed": float(legs["speed"]) * float(arm["speed"]),
		"jump": legs["jump"],
		"armor": arm["armor"],
		"regen": arm["regen"],
		"action": arm["action"],
		"weapon": weapon,
		"cooldown": float(weapon["cooldown"]) / fire,
		"hip": hip * SCALE,
		# Mündung (Höhe über dem Boden): Geschosse fliegen waagerecht in dieser Höhe
		"muzzle": (hip + 0.45) * SCALE,
		# Sitz des Piloten oben auf dem Rumpf und Oberkante seines Kopfes
		"seat": seat,
		"top": seat + PILOT_HEIGHT,
	}


## Schaden je Sekunde bei Dauerfeuer, wenn alles trifft (für die Anzeige beim Bauen).
static func dps(loadout: Dictionary) -> float:
	var s := stats(loadout)
	var w: Dictionary = s["weapon"]
	return float(w["damage"]) * int(w["pellets"]) / float(s["cooldown"])


## Was wirklich ankommt, nach dem Schild.
static func absorb(damage: float, armor: float) -> float:
	return damage * (1.0 - clampf(armor, 0.0, 0.9))


## Richtungen (Gier) aller Geschosse eines Schusses. Auf allen Rechnern gleich: Die Streuung des
## Maschinengewehrs hängt nur von der laufenden Nummer des Schusses ab, nicht vom Zufall.
static func pellet_yaws(weapon_id: String, yaw: float, seq: int) -> Array[float]:
	var w: Dictionary = WEAPONS.get(weapon_id, WEAPONS["mg"])
	var result: Array[float] = []
	var count: int = w["pellets"]
	var spread: float = w["spread"]
	if count <= 1:
		var jitter := fposmod(seq * 0.618034, 1.0) * 2.0 - 1.0
		result.append(yaw + spread * 0.5 * jitter)
		return result
	for i in count:
		result.append(yaw + spread * (float(i) / (count - 1) - 0.5))
	return result


## Waagerechte Flugrichtung zur Gier (Blick nach -Z bei 0, wie Figur und Kamera).
static func forward(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


## Wann (s nach dem Abfeuern) ein Geschoss an eine Wand stößt oder seine Reichweite erreicht.
static func flight_time(origin: Vector3, vel: Vector3, reach: float, obstacles: Array) -> float:
	var speed := vel.length()
	if speed < 0.01:
		return 0.0
	var t_max := reach / speed
	for box: AABB in obstacles:
		var t := segment_box(origin, vel, t_max, box)
		if t >= 0.0 and t < t_max:
			t_max = t
	return t_max


## Erster Zeitpunkt in [0, t_max], an dem origin + vel·t in box liegt (-1 = nie). Startet das
## Geschoss schon darin, gilt 0.
static func segment_box(origin: Vector3, vel: Vector3, t_max: float, box: AABB) -> float:
	var t0 := 0.0
	var t1 := t_max
	for axis in 3:
		var o := origin[axis]
		var v := vel[axis]
		var lo := box.position[axis]
		var hi := box.end[axis]
		if absf(v) < 0.00001:
			if o < lo or o > hi:
				return -1.0
			continue
		var a := (lo - o) / v
		var b := (hi - o) / v
		if a > b:
			var tmp := a
			a = b
			b = tmp
		t0 = maxf(t0, a)
		t1 = minf(t1, b)
		if t0 > t1:
			return -1.0
	return t0


## Trifft das Stück Flugbahn von a nach b einen Mech, der bei base steht (Fußpunkt) und bis top
## über dem Boden reicht? Ergebnis: Anteil der Strecke (0..1) beim Eintritt, -1 = vorbei.
static func hits_mech(a: Vector3, b: Vector3, base: Vector3, top: float, radius := RADIUS) -> float:
	var y := (a.y + b.y) * 0.5
	if y < base.y - 0.3 or y > base.y + top + 0.2:
		return -1.0
	var p := Vector2(base.x, base.z)
	var from := Vector2(a.x, a.z)
	var seg := Vector2(b.x, b.z) - from
	var length_sq := seg.length_squared()
	var f := 0.0 if length_sq < 0.000001 else clampf((p - from).dot(seg) / length_sq, 0.0, 1.0)
	if (from + seg * f).distance_to(p) > radius:
		return -1.0
	# Eintrittspunkt: so weit vor dem nächsten Punkt, wie der Kreis reicht
	var closest := (from + seg * f).distance_to(p)
	var back := sqrt(maxf(0.0, radius * radius - closest * closest))
	return clampf(f - back / maxf(0.001, sqrt(length_sq)), 0.0, 1.0)


## Wer in Reichweite und im Bogen vor dem Angreifer steht (Nahkampf). positions: id -> Fußpunkt.
static func melee_targets(from: Vector3, yaw: float, reach: float, positions: Dictionary) -> Array[int]:
	var result: Array[int] = []
	var fwd := forward(yaw)
	for id: int in positions:
		var to: Vector3 = positions[id] - from
		if absf(to.y) > 2.5:
			continue
		to.y = 0.0
		if to.length() > reach + RADIUS:
			continue
		if to.length() > 0.5 and fwd.angle_to(to) > MELEE_ANGLE:
			continue
		result.append(id)
	return result


## Stoß für einen Nahkampftreffer: weg vom Angreifer, etwas nach oben.
static func knock_impulse(from: Vector3, to: Vector3, strength: float) -> Vector3:
	var flat := Vector3(to.x - from.x, 0.0, to.z - from.z)
	if flat.length() < 0.05:
		flat = Vector3.FORWARD
	return flat.normalized() * strength + Vector3.UP * KNOCK_UP


## Zeile für die Auswahlkarte, z. B. „Tempo 120 %  ·  +45 LP“.
static func card_text(slot: String, id: String) -> String:
	var p := part(slot, id)
	if p.is_empty():
		return ""
	var bits: Array[String] = []
	match slot:
		"legs":
			bits.append(Loc.t("Tempo %d %%") % roundi(float(p["speed"]) * 100.0))
			bits.append(Loc.t("Sprung: nein") if float(p["jump"]) <= 0.0 else Loc.t("Sprung %d %%") % roundi(float(p["jump"]) * 100.0))
			bits.append(Loc.t("%+d LP") % roundi(p["hp"]))
		"arm":
			if float(p["armor"]) > 0.0:
				bits.append(Loc.t("−%d %% Schaden") % roundi(float(p["armor"]) * 100.0))
			if float(p["regen"]) > 0.0:
				bits.append(Loc.t("+%d LP/s bis %d %%") % [roundi(p["regen"]), roundi(REGEN_LIMIT * 100.0)])
			if float(p["fire"]) > 1.0:
				bits.append(Loc.t("Feuerrate +%d %%") % roundi((float(p["fire"]) - 1.0) * 100.0))
			if p["action"] == "punch":
				bits.append(Loc.t("Schlag %d") % roundi(PUNCH_DAMAGE))
			elif p["action"] == "dash":
				bits.append(Loc.t("Sprint alle %.1f s") % DASH_COOLDOWN)
			if float(p["hp"]) != 0.0:
				bits.append(Loc.t("%+d LP") % roundi(p["hp"]))
			if float(p["speed"]) < 1.0:
				bits.append(Loc.t("Tempo %d %%") % roundi(float(p["speed"]) * 100.0))
		"weapon":
			var dmg := "%d×%d" % [p["pellets"], roundi(p["damage"])] if int(p["pellets"]) > 1 else "%d" % roundi(p["damage"])
			bits.append(Loc.t("Schaden %s") % dmg)
			bits.append(Loc.t("Reichweite %d m") % roundi(p["reach"]))
			bits.append(Loc.t("%.1f Schuss/s") % (1.0 / float(p["cooldown"])) if not p["melee"] else Loc.t("%.1f Hiebe/s") % (1.0 / float(p["cooldown"])))
		"module":
			bits.append(Loc.t(p["text"]))
			bits.append(Loc.t("alle %d s") % roundi(p["cooldown"]))
	return "  ·  ".join(bits)
