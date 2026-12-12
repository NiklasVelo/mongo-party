extends RefCounted
## Beschreibung einer Fähigkeit (Werte stehen in der Champion-Datei).

## DIRECTION: Geschoss in Mausrichtung. GROUND: Fläche an einem Ort, wirkt nach `delay`.
## BLINK: sofort an den Zielort springen.
enum Targeting { DIRECTION, GROUND, BLINK }

var name := ""
var description := ""
var targeting := Targeting.DIRECTION
var cooldown := 5.0
## Geschoss: Flugstrecke. Boden/Sprung: weitester Abstand des Ziels vom Champion (in Metern).
var range := 10.0
## Geschoss: Breite (Radius). Boden: Radius der Fläche.
var radius := 0.5
## Boden: Sekunden von der Warnung bis zur Wirkung.
var delay := 0.0
## Geschoss: Meter pro Sekunde.
var speed := 20.0
var damage := 0.0
## Verlangsamung der Getroffenen: Tempo-Faktor (1 = keine) und Dauer in Sekunden.
var slow_factor := 1.0
var slow_time := 0.0
var color := Color.WHITE


func needs_ground_target() -> bool:
	return targeting != Targeting.DIRECTION
