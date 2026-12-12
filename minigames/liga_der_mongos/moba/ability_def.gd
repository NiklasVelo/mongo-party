extends RefCounted
## Beschreibung einer Fähigkeit (Werte stehen in der Champion-Datei).
##
## Zielarten:
## DIRECTION: Geschoss in Mausrichtung (trifft den Ersten oder, mit `pierce`, alle in der Linie).
## GROUND:    Fläche an einem Ort, wirkt nach `delay`.
## BLINK:     sofort an den Zielort (bis `range`), danach Wirkung im Radius `radius` (falls > 0).
## DASH:      wie BLINK, wird aber als Sprung gezeigt (Staub-Spur) und darf Schaden machen.
## SELF:      wirkt sofort um den Champion (Fläche `radius`, kann 0 sein) und auf ihn selbst.
## UNIT:      die Einheit nahe der Maus (bis `range` vom Champion): Gegner, mit `target_allies`
##            Verbündete (auch der Champion selbst).
enum Targeting { DIRECTION, GROUND, BLINK, SELF, DASH, UNIT }

var name := ""
var description := ""
var targeting := Targeting.DIRECTION
var cooldown := 5.0
## Geschoss: Flugstrecke. Boden/Sprung/Einheit: weitester Abstand des Ziels vom Champion (in Metern).
var range := 10.0
## Geschoss: Breite (Radius). Boden/Sprung/Selbst: Radius der Fläche.
var radius := 0.5
## Boden: Sekunden von der Warnung bis zur Wirkung.
var delay := 0.0
## Geschoss: Meter pro Sekunde.
var speed := 20.0
var color := Color.WHITE
## Geschoss durchschlägt (trifft jeden Gegner in der Linie einmal).
var pierce := false
## Einheit: wirkt auf Verbündete statt auf Gegner.
var target_allies := false

# --- Wirkung auf Gegner (nur Champions werden betäubt, festgehalten, zurückgestoßen) ---
var damage := 0.0
## Verlangsamung der Getroffenen: Tempo-Faktor (1 = keine) und Dauer in Sekunden.
var slow_factor := 1.0
var slow_time := 0.0
var stun_time := 0.0
var root_time := 0.0
## Rückstoß vom Mittelpunkt der Wirkung weg (Meter).
var knockback := 0.0
## Zusatzschaden gegen Ziele unter `execute_below` Leben (Anteil), z. B. 0.5 = +50 %.
var execute_below := 0.0
var execute_bonus := 0.0

# --- Wirkung auf Verbündete in der Fläche (Champion selbst eingeschlossen) ---
## Sofortheilung (feste Zahl).
var heal := 0.0
## Schild (feste Zahl) und Dauer.
var ally_shield := 0.0
var ally_shield_time := 0.0
## Tempo-Schub: Faktor und Dauer.
var haste_factor := 1.0
var haste_time := 0.0
## Heilung pro Sekunde und Dauer.
var hot_per_second := 0.0
var hot_time := 0.0

# --- Wirkung nur auf den Champion selbst (Dauer: `buff_time`) ---
## Schild als Anteil des höchsten Lebens.
var self_shield := 0.0
## Angriffstempo-Faktor (1.6 = 60 % schneller).
var self_attack_speed := 1.0
## Anteil des Angriffsschadens, der als Leben zurückkommt.
var self_lifesteal := 0.0
var buff_time := 0.0


func needs_ground_target() -> bool:
	return targeting != Targeting.DIRECTION and targeting != Targeting.SELF


func is_jump() -> bool:
	return targeting == Targeting.BLINK or targeting == Targeting.DASH


func hits_enemies() -> bool:
	return damage > 0.0 or slow_time > 0.0 or stun_time > 0.0 or root_time > 0.0 or knockback > 0.0


func helps_allies() -> bool:
	return heal > 0.0 or ally_shield > 0.0 or haste_time > 0.0 or hot_time > 0.0


func has_self_buff() -> bool:
	return self_shield > 0.0 or self_attack_speed > 1.0 or self_lifesteal > 0.0


## Kurzform zum Anlegen: Werte als Wörterbuch (Schlüssel = Feldnamen oben).
static func build(ability_name: String, text: String, p_targeting: Targeting, values: Dictionary):
	var a = (load("res://minigames/liga_der_mongos/moba/ability_def.gd") as GDScript).new()
	a.name = ability_name
	a.description = text
	a.targeting = p_targeting
	for key: String in values:
		a.set(key, values[key])
	return a
