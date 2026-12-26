# Mongo Fighters: einen neuen Helden hinzufügen

Jeder Held ist **eine Datei** `minigames/mongo_fighters/heroes/<id>.tres`. Mehr braucht es nicht:
Die Heldenauswahl findet alle Dateien im Ordner von selbst (`hero_registry.gd`), auch im
exportierten Spiel. Die Karten in der Auswahl werden schmaler, wenn es mehr als vier Helden gibt.

## So geht's

1. Eine vorhandene Datei kopieren, am besten die, deren Spielstil am nächsten liegt
   (`ruediger.tres` ausgewogen, `brummbaer.tres` schwer, `wiesel.tres` flink, `funkel.tres` Fernkampf).
2. Dateinamen und `id` gleich setzen (nur Kleinbuchstaben und `_`, z. B. `id = "eisfee"` in `eisfee.tres`).
3. Werte, Angriffe und Aussehen anpassen (Tabellen unten). Im Godot-Editor geht das auch per
   Doppelklick auf die Datei im Inspektor.
4. Prüfen: `godot --headless --path . res://tools/mongo_fighters_test.tscn` (Werte vollständig,
   Helden unterscheiden sich, leichter Angriff schneller und schwächer als der schwere …), dann
   einmal mit Bots spielen: `tools/test_run.sh /tmp/mf 8300 mongo_fighters 3 120`.

Ist eine Datei fehlerhaft (Angriff fehlt, `id` passt nicht zum Dateinamen), wird der Held mit einer
Warnung im Log übergangen; das Spiel läuft mit den anderen weiter.

## Werte des Helden (`fighter_hero.gd`)

| Feld | Bedeutung | Bereich der vier Helden |
|---|---|---|
| `title`, `role`, `description` | Name, Spielstil in 2–3 Worten, ein Satz für die Karte | |
| `order` | Platz in der Auswahl (klein = links) | 1–4 |
| `accent` | Kennfarbe (Kartenrahmen, Bodenwelle) | |
| `max_hp` | Leben | 85–130 |
| `walk_speed` | Lauftempo (m/s) | 3,6–6,0 |
| `jump_speed` | Sprungkraft (m/s nach oben, Schwerkraft 28 m/s²) | 8,6–10,5 |
| `air_jumps` | Sprünge in der Luft (1 = Doppelsprung) | 0–1 |
| `knockback_taken` | Faktor für eingesteckten Rückstoß (schwer = kleiner) | 0,6–1,15 |
| `body_scale` | Größe der Figur, die Trefferzone wächst mit | 0,9–1,25 |
| `hides_hat` | Kosmetik-Hüte ausblenden, weil der Held selbst etwas auf dem Kopf trägt | |
| `light`, `heavy`, `special` | die drei Angriffe (nächster Abschnitt) | |
| `parts` | Zierteile (übernächster Abschnitt) | |

## Angriffe (`fighter_move.gd`)

Ein Angriff läuft in drei Abschnitten: `startup` Sekunden ausholen, `active` Sekunden trifft er,
`recovery` Sekunden zurücknehmen. Er trifft höchstens einmal. Koordinaten in Metern ab den Füßen,
x nach vorn.

| Feld | Bedeutung |
|---|---|
| `title` | Name (beim Spezialangriff auf der Karte und im Spiel) |
| `kind` | `0` Nahkampf, `1` Vorstoß (läuft mit `lunge_speed` nach vorn), `2` Geschoss, `3` Bodenwelle (rundum am Boden, Springen hilft) |
| `damage` | Schaden |
| `startup`, `active`, `recovery` | Zeiten in Sekunden |
| `hit_offset`, `hit_size` | Mitte und Größe der Trefferbox (aus der Hocke rückt sie 0,6 m tiefer) |
| `knockback` | Rückstoß (x weg vom Angreifer, y nach oben) |
| `hitstun` | so lange ist der Getroffene wehrlos |
| `cooldown` | Abklingzeit (für Spezialangriffe 2,5–5 s) |
| `air_ok` | auch in der Luft |
| `chip` | Anteil des Schadens, der trotz Blocken durchkommt (Standard 0,2) |
| `projectile_*` | nur Geschoss: Tempo, Flughöhe (über 1,4 m kann man sich drunter wegducken), Größe, Reichweite, Farbe |
| `pose` | Haltung: `jab`, `hook`, `kick`, `uppercut`, `slam`, `cast`, `slash`, `dash`, `spin` |
| `sound` | Geräusch beim Ausholen, Name aus `core/sfx.gd` (leer = keins) |

Faustregeln: Der leichte Angriff ist schneller und schwächer als der schwere (der Test prüft das),
kein Angriff dauert über 1,5 s, Schaden höchstens 25. Der leichte Angriff sollte nach dem Treffer
nicht mehr Vorteil bringen, als die Benommenheit dauert (`hitstun` höchstens `startup + recovery`), sonst
trifft Dauerklicken immer wieder; spätestens die Kombo-Grenze in `fight_rules.gd` (4 Treffer in Folge,
dann bricht der Getroffene aus) beendet jede Folge. Als Vergleich gilt der Schaden pro Sekunde
(`damage / (startup + active + recovery)`): leicht etwa 14–19, schwer etwa 16–19. Wer schneller läuft oder
mehr springt, gehört an den unteren Rand.

## Zierteile (`fighter_part.gd`)

Einfache Körper, die an einem Teil der Spielfigur hängen. Die Figur selbst bleibt in der
Spielerfarbe; die Zierteile machen den Helden erkennbar (Helm, Hut, Handschuhe, Gürtel …).

| Feld | Bedeutung |
|---|---|
| `shape` | `0` Quader, `1` Kugel, `2` Zylinder, `3` Kegel |
| `attach` | `head`, `torso`, `arm_l`, `arm_r`, `leg_l`, `leg_r` oder `root` (ganze Figur) |
| `size` | Maße (Quader: Breite, Höhe, Tiefe; sonst x = Durchmesser, y = Höhe; Zylinder: z = Durchmesser oben) |
| `offset`, `rotation_deg` | Lage zum Teil der Figur; vorn ist −z. Arme und Beine hängen am Gelenk, die Hand liegt bei y = −0,57 |
| `color` oder `player_color` + `tint` | feste Farbe oder Spielerfarbe (aufgehellt/abgedunkelt) |
| `glow` | Leuchten (über 1 glüht es) |

Maße der Figur: Rumpf 0,62 × 0,7 × 0,4 (Mitte 1,0 m hoch), Kopf 0,52 × 0,5 × 0,48 (Mitte 1,62 m),
Arme 0,6 lang (Schulter 1,3 m), Beine 0,65 lang (Hüfte 0,65 m).

## Eine neue Haltung

Reichen die Haltungen nicht, kommt eine neue in `fighter_view.gd`, `attack_pose()`: je eine Pose
fürs Ausholen (`wind`) und fürs Zuschlagen (`hit`) mit Armen (vor, seitlich), Beinen, Neigung
(`lean`, + = zurück), Drehung (`twist`) und Höhe (`y`).

## Hinweiszeile im Kampf

Für Neulinge zeigt die Zeile unten nur zwei Tasten in großer Schrift: Schlag (`primary`) und Spezial
(`interact`), gebaut in `MongoFighters.fight_hint()`. Springen, Ducken, Blocken und der schwere
Schlag (`aim`) gelten unverändert, stehen aber nicht mehr dort (Regeln und Balance unberührt).
