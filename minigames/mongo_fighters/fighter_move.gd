extends Resource
## Ein Angriff eines Helden (leicht, schwer oder Spezial) für Mongo Fighters.
## Steht als Unterressource in der Helden-Datei (heroes/<id>.tres), Anleitung: docs/mongo_fighters.md.
##
## Ablauf eines Angriffs: `startup` Sekunden Ausholen, `active` Sekunden trifft die Trefferbox,
## `recovery` Sekunden Zurücknehmen. Ein Angriff trifft höchstens einmal.
## Koordinaten in Metern, x nach vorn (Blickrichtung), y nach oben ab den Füßen.

enum Kind {
	MELEE, ## Trefferbox vor der Figur
	LUNGE, ## wie MELEE, die Figur schießt dabei mit lunge_speed nach vorn
	PROJECTILE, ## wirft ein Geschoss (projectile_*), das über den Boden fliegt
	SHOCKWAVE, ## Trefferbox rund um die Figur am Boden: wer springt, entkommt
}

## Anzeigename, z. B. "Feuerball" (steht in der Heldenauswahl beim Spezialangriff).
@export var title := ""
@export var kind: Kind = Kind.MELEE
## Schaden in Lebenspunkten.
@export var damage := 8.0
@export var startup := 0.12
@export var active := 0.08
@export var recovery := 0.2
## Mitte der Trefferbox relativ zu den Füßen (x nach vorn) und ihre Größe.
@export var hit_offset := Vector2(0.75, 1.35)
@export var hit_size := Vector2(0.7, 0.4)
## Rückstoß beim Getroffenen (x weg vom Angreifer, y nach oben) in m/s.
@export var knockback := Vector2(3.0, 0.0)
## So lange kann sich der Getroffene nicht wehren (Sekunden).
@export var hitstun := 0.3
## Erst nach so vielen Sekunden wieder einsetzbar (gezählt ab Beginn).
@export var cooldown := 0.0
## Auch in der Luft möglich?
@export var air_ok := true
## Wird der Angriff geblockt, kommt nur dieser Anteil des Schadens durch.
@export_range(0.0, 1.0) var chip := 0.2
## LUNGE: Tempo nach vorn während active (m/s).
@export var lunge_speed := 0.0
## PROJECTILE: Tempo (m/s), Flughöhe über dem Boden, Größe und Reichweite.
@export var projectile_speed := 9.0
@export var projectile_height := 1.35
@export var projectile_size := 0.45
@export var projectile_range := 12.0
@export var projectile_color := Color(1.0, 0.5, 0.1)
## Haltung der Figur (fighter_view.gd): jab, hook, kick, uppercut, slam, cast, slash, dash, spin.
@export var pose := "jab"
## Geräusch beim Ausholen (Name aus core/sfx.gd, leer = keins).
@export var sound := ""


func total() -> float:
	return startup + active + recovery


## Liegt die Zeit t (seit Beginn) im Trefferfenster?
func is_active_at(t: float) -> bool:
	return t >= startup and t < startup + active
