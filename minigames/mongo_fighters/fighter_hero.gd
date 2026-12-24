extends Resource
## Ein Held für Mongo Fighters: Werte, drei Angriffe und Aussehen. Eine Datei pro Held:
## minigames/mongo_fighters/heroes/<id>.tres. Neue Datei hineinlegen genügt, die Heldenauswahl
## findet sie von selbst (hero_registry.gd). Anleitung: docs/mongo_fighters.md.

const FighterMove := preload("res://minigames/mongo_fighters/fighter_move.gd")
const FighterPart := preload("res://minigames/mongo_fighters/fighter_part.gd")

## Eindeutige Kennung, gleich dem Dateinamen ohne .tres (z. B. "brocken").
@export var id := ""
@export var title := ""
## Spielstil in zwei, drei Worten, z. B. "schwer und stark".
@export var role := ""
## Ein Satz für die Heldenauswahl.
@export_multiline var description := ""
## Reihenfolge in der Auswahl (kleiner = weiter links).
@export var order := 0
## Kennfarbe für Karte und Effekte.
@export var accent := Color(1, 0.8, 0.2)

@export_group("Werte") # noloc
@export var max_hp := 100.0
@export var walk_speed := 4.5
@export var jump_speed := 9.5
## Zusätzliche Sprünge in der Luft (1 = Doppelsprung).
@export_range(0, 2) var air_jumps := 0
## Rückstoß, den dieser Held einsteckt, wird damit multipliziert (schwer = kleiner).
@export var knockback_taken := 1.0

@export_group("Angriffe") # noloc
@export var light: FighterMove
@export var heavy: FighterMove
@export var special: FighterMove

@export_group("Aussehen") # noloc
## Hüte und Haare aus der Kosmetik ausblenden, weil der Held selbst etwas auf dem Kopf trägt.
@export var hides_hat := false
## Größe der Figur (1 = normal). Die Trefferzone wächst mit.
@export var body_scale := Vector3.ONE
@export var parts: Array[FighterPart] = []


## Angriff nach Schlüssel ("light", "heavy", "special") oder null.
func move(key: String) -> FighterMove:
	match key:
		"light":
			return light
		"heavy":
			return heavy
		"special":
			return special
	return null


## Leer = in Ordnung, sonst eine Beschreibung des Fehlers (für den Test und die Registry).
func problems() -> String: # noloc
	if id == "" or title == "":
		return "id oder title fehlt"
	if max_hp <= 0.0 or walk_speed <= 0.0 or jump_speed <= 0.0:
		return "Werte müssen größer als 0 sein"
	for key in ["light", "heavy", "special"]:
		var m := move(key)
		if m == null:
			return "Angriff %s fehlt" % key
		if m.total() <= 0.0 or m.active <= 0.0 or m.damage < 0.0:
			return "Angriff %s hat ungültige Zeiten oder Schaden" % key
	return ""
